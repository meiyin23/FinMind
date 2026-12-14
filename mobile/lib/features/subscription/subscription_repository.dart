import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../core/api_client.dart';
import 'subscription_status.dart';

const _revenueCatPublicApiKey = 'appl_GlfrZhHKuMIKBbHBVCZzRyxuufj';

class SubscriptionRepository {
  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  SubscriptionRepository({FirebaseAuth? auth, FirebaseFirestore? firestore})
    : _auth = auth ?? FirebaseAuth.instance,
      _firestore = firestore ?? FirebaseFirestore.instance;

  static Future<void> configure() async {
    await Purchases.setLogLevel(kReleaseMode ? LogLevel.error : LogLevel.debug);
    await Purchases.configure(PurchasesConfiguration(_revenueCatPublicApiKey));
  }

  Future<void> logIn(String uid) => Purchases.logIn(uid);

  Future<void> logOut() => Purchases.logOut();

  Stream<SubscriptionStatus> watchStatus() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return Stream.value(SubscriptionStatus.free());
    return _firestore
        .collection('subscriptions')
        .doc(uid)
        .snapshots()
        .map(
          (doc) => SubscriptionStatus.fromFirestore(doc.data(), DateTime.now()),
        )
        .transform(
          StreamTransformer<
            SubscriptionStatus,
            SubscriptionStatus
          >.fromHandlers(
            handleError: (error, stackTrace, sink) =>
                sink.add(SubscriptionStatus.free()),
          ),
        );
  }

  Future<SubscriptionStatus> _latestStatus() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return SubscriptionStatus.free();
    try {
      final doc = await _firestore.collection('subscriptions').doc(uid).get();
      return SubscriptionStatus.fromFirestore(doc.data(), DateTime.now());
    } catch (_) {
      // If the subscription doc can't be read (e.g. rules not yet deployed,
      // transient network issue), never let that silently block scanning or
      // forecasting — fail open to the free-tier default instead. The
      // backend's own quota check on the actual request is the real
      // enforcement; this is only a soft client-side pre-check.
      return SubscriptionStatus.free();
    }
  }

  Future<SubscriptionStatus> fetchStatus() => _latestStatus();

  Future<bool> canScan() async => (await _latestStatus()).canScan;

  Future<bool> canForecast() async => (await _latestStatus()).canForecast;

  Future<bool> canGroupScan() async => (await _latestStatus()).canGroupScan;

  Future<Offerings> fetchOfferings() => Purchases.getOfferings();

  Future<void> purchase(Package package) async {
    await Purchases.purchase(PurchaseParams.package(package));
    await _syncWithBackend();
  }

  Future<void> restore() async {
    await Purchases.restorePurchases();
    await _syncWithBackend();
  }

  Future<void> _syncWithBackend() async {
    final idToken = await _auth.currentUser?.getIdToken();
    if (idToken == null) return;
    await ApiClient().post(
      '/subscription/sync',
      idToken: idToken,
      body: const {},
    );
  }
}
