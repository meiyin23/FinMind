import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/subscription/subscription_status.dart';

void main() {
  final now = DateTime(2026, 6, 15);

  group('SubscriptionStatus.fromFirestore', () {
    test('treats a null doc as free with full quota', () {
      final status = SubscriptionStatus.fromFirestore(null, now);
      expect(status.scanForecastActive, false);
      expect(status.groupPoolActive, false);
      expect(status.scansRemaining, 5);
      expect(status.forecastsRemaining, 3);
      expect(status.canScan, true);
      expect(status.canForecast, true);
    });

    test('free tier exhausted after hitting both limits', () {
      final status = SubscriptionStatus.fromFirestore({
        'entitlements': <String, dynamic>{},
        'scanCountThisPeriod': 5,
        'forecastCountThisPeriod': 3,
        'usagePeriodStart': Timestamp.fromDate(DateTime.utc(2026, 6, 1)),
      }, now);
      expect(status.scanForecastActive, false);
      expect(status.scansRemaining, 0);
      expect(status.forecastsRemaining, 0);
      expect(status.canScan, false);
      expect(status.canForecast, false);
    });

    test(
      'stale counts from a prior calendar month do not block scanning, '
      'mirroring the backend calendar-month reset',
      () {
        final status = SubscriptionStatus.fromFirestore({
          'entitlements': <String, dynamic>{},
          'scanCountThisPeriod': 5,
          'forecastCountThisPeriod': 3,
          'usagePeriodStart': Timestamp.fromDate(DateTime.utc(2026, 5, 20)),
        }, now);
        expect(status.scansRemaining, 5);
        expect(status.forecastsRemaining, 3);
        expect(status.canScan, true);
        expect(status.canForecast, true);
      },
    );

    test(
      'counts from earlier in the same calendar month still count toward the limit',
      () {
        final status = SubscriptionStatus.fromFirestore({
          'entitlements': <String, dynamic>{},
          'scanCountThisPeriod': 5,
          'usagePeriodStart': Timestamp.fromDate(DateTime.utc(2026, 6, 1)),
        }, now);
        expect(status.scansRemaining, 0);
        expect(status.canScan, false);
      },
    );

    test(
      'a missing usagePeriodStart is treated as elapsed (never used this period yet)',
      () {
        final status = SubscriptionStatus.fromFirestore({
          'entitlements': <String, dynamic>{},
          'scanCountThisPeriod': 5,
        }, now);
        expect(status.scansRemaining, 5);
        expect(status.canScan, true);
      },
    );

    test(
      'scan_forecast with a future expiry unlocks scanning/forecast regardless of counters',
      () {
        final status = SubscriptionStatus.fromFirestore({
          'entitlements': {
            'scan_forecast': {
              'active': true,
              'expiresAt': Timestamp.fromDate(
                now.add(const Duration(days: 10)),
              ),
            },
          },
          'scanCountThisPeriod': 999,
          'forecastCountThisPeriod': 999,
        }, now);
        expect(status.scanForecastActive, true);
        expect(status.groupPoolActive, false);
        expect(status.canScan, true);
        expect(status.canForecast, true);
        expect(status.scansRemaining, -1);
      },
    );

    test('scan_forecast with a past expiry is treated as expired/free', () {
      final status = SubscriptionStatus.fromFirestore({
        'entitlements': {
          'scan_forecast': {
            'active': true,
            'expiresAt': Timestamp.fromDate(
              now.subtract(const Duration(days: 1)),
            ),
          },
        },
        'scanCountThisPeriod': 5,
        'forecastCountThisPeriod': 0,
        'usagePeriodStart': Timestamp.fromDate(DateTime.utc(2026, 6, 1)),
      }, now);
      expect(status.scanForecastActive, false);
      expect(status.canScan, false);
      expect(status.canForecast, true);
    });

    test('scan_forecast with a null (non-expiring) expiry stays active', () {
      final status = SubscriptionStatus.fromFirestore({
        'entitlements': {
          'scan_forecast': {'active': true, 'expiresAt': null},
        },
      }, now);
      expect(status.scanForecastActive, true);
    });

    test('group_pool and scan_forecast are independent entitlements', () {
      final status = SubscriptionStatus.fromFirestore({
        'entitlements': {
          'group_pool': {'active': true, 'expiresAt': null},
        },
      }, now);
      expect(status.groupPoolActive, true);
      expect(status.scanForecastActive, false);
    });

    test(
      'an entitlement marked active:false is not active even with no expiry',
      () {
        final status = SubscriptionStatus.fromFirestore({
          'entitlements': {
            'scan_forecast': {'active': false, 'expiresAt': null},
          },
        }, now);
        expect(status.scanForecastActive, false);
      },
    );

    test('group scan quota is tracked and unlocked independently of the '
        '2-group creation cap', () {
      final free = SubscriptionStatus.fromFirestore({
        'entitlements': <String, dynamic>{},
        'groupScanCountThisPeriod': 5,
        'usagePeriodStart': Timestamp.fromDate(DateTime.utc(2026, 6, 1)),
      }, now);
      expect(free.groupScansRemaining, 0);
      expect(free.canGroupScan, false);

      final subscribed = SubscriptionStatus.fromFirestore({
        'entitlements': {
          'group_pool': {'active': true, 'expiresAt': null},
        },
        'groupScanCountThisPeriod': 999,
      }, now);
      expect(subscribed.canGroupScan, true);
      expect(subscribed.groupScansRemaining, -1);

      final untouched = SubscriptionStatus.fromFirestore({
        'entitlements': <String, dynamic>{},
      }, now);
      expect(untouched.groupScansRemaining, 5);
      expect(untouched.canGroupScan, true);
    });
  });
}
