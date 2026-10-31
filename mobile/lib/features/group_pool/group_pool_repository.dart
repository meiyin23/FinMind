import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../core/api_client.dart';
import 'models.dart';
import 'settlement.dart';

class ReceiptItemDraft {
  final String name;
  final double amount;
  ReceiptItemDraft({required this.name, required this.amount});
}

class GroupReceiptScanResult {
  final String merchantName;
  final List<ReceiptItemDraft> items;
  final double total;
  final String currency;
  final double? originalTotal;
  final String? originalCurrency;
  final DateTime? transactionDate;

  GroupReceiptScanResult({
    required this.merchantName,
    required this.items,
    required this.total,
    required this.currency,
    required this.originalTotal,
    required this.originalCurrency,
    required this.transactionDate,
  });

  factory GroupReceiptScanResult.fromJson(Map<String, dynamic> json) {
    return GroupReceiptScanResult(
      merchantName: json['merchant_name'] as String? ?? 'Receipt',
      items: (json['items'] as List? ?? const [])
          .map(
            (e) => ReceiptItemDraft(
              name: e['name'] as String? ?? 'Item',
              amount: (e['amount'] as num?)?.toDouble() ?? 0,
            ),
          )
          .toList(),
      total: (json['total'] as num?)?.toDouble() ?? 0,
      currency: json['currency'] as String? ?? 'MYR',
      originalTotal: (json['original_total'] as num?)?.toDouble(),
      originalCurrency: json['original_currency'] as String?,
      transactionDate: DateTime.tryParse(
        json['transaction_date'] as String? ?? '',
      ),
    );
  }
}

const _inviteCodeChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

String _generateInviteCode() {
  final rand = Random.secure();
  return List.generate(
    6,
    (_) => _inviteCodeChars[rand.nextInt(_inviteCodeChars.length)],
  ).join();
}

const _placeholderIdChars = 'abcdefghijklmnopqrstuvwxyz0123456789';

String _generatePlaceholderUid() {
  final rand = Random.secure();
  final suffix = List.generate(
    20,
    (_) => _placeholderIdChars[rand.nextInt(_placeholderIdChars.length)],
  ).join();
  return 'placeholder_$suffix';
}

/// Computes the minimum amount owed/owed-back per member from an expense
/// list + the full split list (positive = net amount owed *to* this
/// member; negative = net amount this member owes). Purely a client-side
/// aggregation over live Firestore streams, same pattern as the Dashboard's
/// spend totals — no stored aggregate to trust.
Map<String, double> computeGroupBalances(
  List<GroupExpenseModel> expenses,
  List<ExpenseSplitModel> splits,
) {
  final balances = <String, double>{};
  for (final e in expenses) {
    balances[e.paidByUid] = (balances[e.paidByUid] ?? 0) + e.amount;
  }
  for (final s in splits) {
    balances[s.memberUid] = (balances[s.memberUid] ?? 0) - s.amount;
  }
  return balances;
}

/// Same as [computeGroupBalances], but nets out already-paid settlement
/// transactions (FR-06q) — a paid transfer from A to B reduces what A owes
/// and what B is owed by the same amount, exactly as if it were reversing
/// part of the underlying expense splits.
Map<String, double> computeNetGroupBalances(
  List<GroupExpenseModel> expenses,
  List<ExpenseSplitModel> splits,
  List<SettlementTransactionModel> paidSettlements,
) {
  final balances = computeGroupBalances(expenses, splits);
  for (final s in paidSettlements) {
    balances[s.fromUid] = (balances[s.fromUid] ?? 0) + s.amount;
    balances[s.toUid] = (balances[s.toUid] ?? 0) - s.amount;
  }
  return balances;
}

class GroupPoolRepository {
  final FirebaseFirestore _firestore;
  final String _uid;

  GroupPoolRepository({FirebaseFirestore? firestore, String? uid})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _uid = uid ?? FirebaseAuth.instance.currentUser?.uid ?? '';

  Stream<List<GroupModel>> myGroups() {
    return _firestore
        .collection('groups')
        .where('memberUids', arrayContains: _uid)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(GroupModel.fromDoc).toList());
  }

  Future<void> createGroup(String name, {String currency = 'MYR'}) async {
    final user = FirebaseAuth.instance.currentUser!;
    final inviteCode = _generateInviteCode();
    final groupRef = await _firestore.collection('groups').add({
      'name': name,
      'ownerUid': _uid,
      'inviteCode': inviteCode,
      'memberUids': [_uid],
      'currency': currency,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await _firestore.collection('groupMembers').add({
      'groupId': groupRef.id,
      'uid': _uid,
      'displayName': _displayName(user),
      'role': 'owner',
      'joinedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Owner-only (enforced by Security Rules — see FR-06i). Renames the
  /// group and/or changes its currency.
  Future<void> updateGroupSettings({
    required String groupId,
    required String name,
    required String currency,
  }) {
    return _firestore.collection('groups').doc(groupId).update({
      'name': name,
      'currency': currency,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// Returns an error message on failure, or null on success (including
  /// "already a member" — treated as a success, not an error).
  Future<String?> joinGroupByCode(String inviteCode) async {
    final user = FirebaseAuth.instance.currentUser!;
    final code = inviteCode.trim().toUpperCase();
    if (code.isEmpty) return 'Enter an invite code.';

    final query = await _firestore
        .collection('groups')
        .where('inviteCode', isEqualTo: code)
        .limit(1)
        .get();
    if (query.docs.isEmpty) return 'Invalid invite code.';

    final groupDoc = query.docs.first;
    final memberUids = List<String>.from(
      groupDoc.data()['memberUids'] as List? ?? const [],
    );
    if (memberUids.contains(_uid)) return null;

    await groupDoc.reference.update({
      'memberUids': FieldValue.arrayUnion([_uid]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await _firestore.collection('groupMembers').add({
      'groupId': groupDoc.id,
      'uid': _uid,
      'displayName': _displayName(user),
      'role': 'member',
      'joinedAt': FieldValue.serverTimestamp(),
    });
    return null;
  }

  Future<void> addPlaceholderMember({
    required String groupId,
    required String displayName,
  }) async {
    final name = displayName.trim();
    if (name.isEmpty) return;
    final placeholderUid = _generatePlaceholderUid();
    await _firestore.collection('groups').doc(groupId).update({
      'memberUids': FieldValue.arrayUnion([placeholderUid]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    await _firestore.collection('groupMembers').add({
      'groupId': groupId,
      'uid': placeholderUid,
      'displayName': name,
      'role': 'member',
      'isPlaceholder': true,
      'joinedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> removeMember({
    required String groupId,
    required String memberDocId,
    required String memberUid,
  }) async {
    await _firestore.collection('groupMembers').doc(memberDocId).delete();
    await _firestore.collection('groups').doc(groupId).update({
      'memberUids': FieldValue.arrayRemove([memberUid]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<List<GroupMemberModel>> groupMembers(String groupId) {
    return _firestore
        .collection('groupMembers')
        .where('groupId', isEqualTo: groupId)
        .snapshots()
        .map((snap) => snap.docs.map(GroupMemberModel.fromDoc).toList());
  }

  Stream<List<GroupExpenseModel>> groupExpenses(String groupId) {
    return _firestore
        .collection('expenses')
        .where('groupId', isEqualTo: groupId)
        .orderBy('date', descending: true)
        .snapshots()
        .map((snap) => snap.docs.map(GroupExpenseModel.fromDoc).toList());
  }

  Stream<List<ExpenseSplitModel>> groupExpenseSplits(String groupId) {
    return _firestore
        .collection('expenseSplits')
        .where('groupId', isEqualTo: groupId)
        .snapshots()
        .map((snap) => snap.docs.map(ExpenseSplitModel.fromDoc).toList());
  }

  Stream<List<ExpenseSplitModel>> expenseSplitsFor(
    String expenseId,
    String groupId,
  ) {
    return _firestore
        .collection('expenseSplits')
        .where('expenseId', isEqualTo: expenseId)
        .where('groupId', isEqualTo: groupId)
        .snapshots()
        .map((snap) => snap.docs.map(ExpenseSplitModel.fromDoc).toList());
  }

  Stream<List<SettlementTransactionModel>> settlementTransactions(
    String groupId,
  ) {
    return _firestore
        .collection('settlementTransactions')
        .where('groupId', isEqualTo: groupId)
        .snapshots()
        .map(
          (snap) => snap.docs.map(SettlementTransactionModel.fromDoc).toList(),
        );
  }

  Future<void> markSettlementPaid({
    required String groupId,
    required String fromUid,
    required String toUid,
    required double amount,
  }) {
    return _firestore.collection('settlementTransactions').add({
      'groupId': groupId,
      'fromUid': fromUid,
      'toUid': toUid,
      'amount': amount,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  /// Marks every transfer in [transfers] as paid in a single batch — "settle
  /// the whole trip" in one action, as opposed to [markSettlementPaid]
  /// settling just one transfer at a time.
  Future<void> markAllSettlementsPaid({
    required String groupId,
    required List<SettlementTransfer> transfers,
  }) async {
    final batch = _firestore.batch();
    for (final t in transfers) {
      final ref = _firestore.collection('settlementTransactions').doc();
      batch.set(ref, {
        'groupId': groupId,
        'fromUid': t.fromUid,
        'toUid': t.toUid,
        'amount': t.amount,
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  /// Reverses a mark-as-paid action, moving the transfer back to the
  /// unsettled list.
  Future<void> unsettlePayment(String settlementId) {
    return _firestore
        .collection('settlementTransactions')
        .doc(settlementId)
        .delete();
  }

  /// Splits [amount] evenly across [memberUids], rounding each share to 2
  /// decimal places and assigning the last member any rounding remainder
  /// so the shares always sum exactly to [amount].
  Future<void> addExpense({
    required String groupId,
    required String description,
    required double amount,
    required String currency,
    required String paidByUid,
    required SplitMethod splitMethod,
    required Map<String, double> splitsByUid,
    DateTime? date,
    String entryMethod = 'manual',
    List<ReceiptItemDraft>? items,
    List<List<String>>? itemAssignedToUids,
  }) async {
    final expenseRef = _firestore.collection('expenses').doc();
    final batch = _firestore.batch();
    batch.set(expenseRef, {
      'groupId': groupId,
      'description': description,
      'amount': amount,
      'currency': currency,
      'paidByUid': paidByUid,
      'splitMethod': splitMethodToString(splitMethod),
      'date': Timestamp.fromDate(date ?? DateTime.now()),
      'entryMethod': entryMethod,
      'createdAt': FieldValue.serverTimestamp(),
    });
    _writeSplitsAndItems(
      batch: batch,
      expenseId: expenseRef.id,
      groupId: groupId,
      splitsByUid: splitsByUid,
      items: items,
      itemAssignedToUids: itemAssignedToUids,
    );
    await batch.commit();
  }

  /// Updates a previously saved expense in place (FR-06d) — the expense
  /// doc's own fields are updated directly, while its `expenseSplits`/
  /// `expenseItems` are dropped and rewritten from scratch rather than
  /// diffed, since the split method or item list may have changed entirely.
  Future<void> updateExpense({
    required String expenseId,
    required String groupId,
    required String description,
    required double amount,
    required String currency,
    required String paidByUid,
    required SplitMethod splitMethod,
    required Map<String, double> splitsByUid,
    DateTime? date,
    String entryMethod = 'manual',
    List<ReceiptItemDraft>? items,
    List<List<String>>? itemAssignedToUids,
  }) async {
    final expenseRef = _firestore.collection('expenses').doc(expenseId);
    final batch = _firestore.batch();
    batch.update(expenseRef, {
      'description': description,
      'amount': amount,
      'currency': currency,
      'paidByUid': paidByUid,
      'splitMethod': splitMethodToString(splitMethod),
      'date': Timestamp.fromDate(date ?? DateTime.now()),
      'entryMethod': entryMethod,
    });
    final oldSplits = await _firestore
        .collection('expenseSplits')
        .where('expenseId', isEqualTo: expenseId)
        .where('groupId', isEqualTo: groupId)
        .get();
    for (final doc in oldSplits.docs) {
      batch.delete(doc.reference);
    }
    final oldItems = await _firestore
        .collection('expenseItems')
        .where('expenseId', isEqualTo: expenseId)
        .where('groupId', isEqualTo: groupId)
        .get();
    for (final doc in oldItems.docs) {
      batch.delete(doc.reference);
    }
    _writeSplitsAndItems(
      batch: batch,
      expenseId: expenseId,
      groupId: groupId,
      splitsByUid: splitsByUid,
      items: items,
      itemAssignedToUids: itemAssignedToUids,
    );
    await batch.commit();
  }

  /// Deletes an expense along with its `expenseSplits`/`expenseItems`, so
  /// no orphaned split or item documents are left behind for group
  /// balances to keep reading.
  Future<void> deleteExpense(String expenseId, String groupId) async {
    final batch = _firestore.batch();
    batch.delete(_firestore.collection('expenses').doc(expenseId));
    final oldSplits = await _firestore
        .collection('expenseSplits')
        .where('expenseId', isEqualTo: expenseId)
        .where('groupId', isEqualTo: groupId)
        .get();
    for (final doc in oldSplits.docs) {
      batch.delete(doc.reference);
    }
    final oldItems = await _firestore
        .collection('expenseItems')
        .where('expenseId', isEqualTo: expenseId)
        .where('groupId', isEqualTo: groupId)
        .get();
    for (final doc in oldItems.docs) {
      batch.delete(doc.reference);
    }
    await batch.commit();
  }

  void _writeSplitsAndItems({
    required WriteBatch batch,
    required String expenseId,
    required String groupId,
    required Map<String, double> splitsByUid,
    List<ReceiptItemDraft>? items,
    List<List<String>>? itemAssignedToUids,
  }) {
    for (final entry in splitsByUid.entries) {
      final splitRef = _firestore.collection('expenseSplits').doc();
      batch.set(splitRef, {
        'expenseId': expenseId,
        'groupId': groupId,
        'memberUid': entry.key,
        'amount': entry.value,
      });
    }
    if (items != null && itemAssignedToUids != null) {
      for (var i = 0; i < items.length; i++) {
        final itemRef = _firestore.collection('expenseItems').doc();
        batch.set(itemRef, {
          'expenseId': expenseId,
          'groupId': groupId,
          'name': items[i].name,
          'amount': items[i].amount,
          'assignedToUids': itemAssignedToUids[i],
        });
      }
    }
  }

  Stream<List<GroupExpenseItemModel>> expenseItems(
    String expenseId,
    String groupId,
  ) {
    return _firestore
        .collection('expenseItems')
        .where('expenseId', isEqualTo: expenseId)
        .where('groupId', isEqualTo: groupId)
        .snapshots()
        .map((snap) => snap.docs.map(GroupExpenseItemModel.fromDoc).toList());
  }

  /// Divides each item's amount evenly across whoever it's assigned to —
  /// one person if they didn't share it, several if they did — and sums
  /// those shares onto each member for an itemized split (FR-06k).
  static Map<String, double> itemizedSplit(
    List<ReceiptItemDraft> items,
    List<List<String>> assignedToUids,
  ) {
    final splits = <String, double>{};
    for (var i = 0; i < items.length; i++) {
      final sharers = assignedToUids[i];
      if (sharers.isEmpty) continue;
      final share = items[i].amount / sharers.length;
      for (final uid in sharers) {
        splits[uid] = (splits[uid] ?? 0) + share;
      }
    }
    return {
      for (final entry in splits.entries)
        entry.key: double.parse(entry.value.toStringAsFixed(2)),
    };
  }

  Future<GroupReceiptScanResult> scanReceiptForItems({
    required List<int> fileBytes,
    required String filename,
    required String targetCurrency,
  }) async {
    final idToken = await FirebaseAuth.instance.currentUser!.getIdToken();
    final response = await ApiClient().postFile(
      '/groups/scan-receipt',
      idToken: idToken!,
      fileBytes: fileBytes,
      filename: filename,
      fields: {'target_currency': targetCurrency},
    );
    return GroupReceiptScanResult.fromJson(response);
  }

  static Map<String, double> equalSplit(
    double amount,
    List<String> memberUids,
  ) {
    final n = memberUids.length;
    if (n == 0) return {};
    final baseShare = double.parse((amount / n).toStringAsFixed(2));
    final splits = <String, double>{};
    double assigned = 0;
    for (var i = 0; i < n; i++) {
      if (i == n - 1) {
        splits[memberUids[i]] = double.parse(
          (amount - assigned).toStringAsFixed(2),
        );
      } else {
        splits[memberUids[i]] = baseShare;
        assigned += baseShare;
      }
    }
    return splits;
  }

  String _displayName(User user) {
    final name = user.displayName?.trim();
    if (name != null && name.isNotEmpty) return name;
    return user.email ?? 'Member';
  }
}
