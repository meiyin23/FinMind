import 'package:flutter_test/flutter_test.dart';
import 'package:mobile/features/group_pool/settlement.dart';

void main() {
  group('computeMinimumTransfers', () {
    test('two people, simple debt', () {
      final transfers = computeMinimumTransfers({'a': -30, 'b': 30});
      expect(transfers, hasLength(1));
      expect(transfers.single.fromUid, 'a');
      expect(transfers.single.toUid, 'b');
      expect(transfers.single.amount, 30);
    });

    test('everyone already settled produces no transfers', () {
      final transfers = computeMinimumTransfers({'a': 0, 'b': 0, 'c': 0});
      expect(transfers, isEmpty);
    });

    test('balances within a cent of zero are ignored', () {
      final transfers = computeMinimumTransfers({'a': 0.005, 'b': -0.005});
      expect(transfers, isEmpty);
    });

    test('three people nets to fewer transfers than naive pairwise settling', () {
      // a owes 50, b owes 30, c is owed 80 — naive pairwise settling (a->c,
      // b->c) already happens to be minimal here (2 transfers), but the
      // real assertion is that the money moves correctly, not just the count.
      final transfers = computeMinimumTransfers({
        'a': -50,
        'b': -30,
        'c': 80,
      });
      final totalToC = transfers
          .where((t) => t.toUid == 'c')
          .fold<double>(0, (sum, t) => sum + t.amount);
      expect(totalToC, 80);
      expect(transfers.every((t) => t.toUid == 'c'), isTrue);
    });

    test('four people resolves in at most n-1 transfers', () {
      // a owes 10, b owes 20, c is owed 5, d is owed 25 — classic case
      // where naive pairwise settling would take more than 3 transfers.
      final transfers = computeMinimumTransfers({
        'a': -10,
        'b': -20,
        'c': 5,
        'd': 25,
      });
      expect(transfers.length, lessThanOrEqualTo(3));

      // No money is created or destroyed: net effect per person must match
      // the original balance.
      final net = <String, double>{};
      for (final t in transfers) {
        net[t.fromUid] = (net[t.fromUid] ?? 0) - t.amount;
        net[t.toUid] = (net[t.toUid] ?? 0) + t.amount;
      }
      expect(net['a'], closeTo(-10, 0.01));
      expect(net['b'], closeTo(-20, 0.01));
      expect(net['c'], closeTo(5, 0.01));
      expect(net['d'], closeTo(25, 0.01));
    });

    test('amounts round to 2 decimal places', () {
      final transfers = computeMinimumTransfers({
        'a': -33.333,
        'b': 33.333,
      });
      expect(transfers.single.amount, 33.33);
    });

    test('never produces a transfer to/from the same person', () {
      final transfers = computeMinimumTransfers({
        'a': -10,
        'b': -10,
        'c': 20,
      });
      for (final t in transfers) {
        expect(t.fromUid, isNot(equals(t.toUid)));
      }
    });
  });
}

