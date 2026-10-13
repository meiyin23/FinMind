import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'models.dart';

const _inviteCodeChars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

String _generateInviteCode() {
  final rand = Random.secure();
  return List.generate(
    6,
    (_) => _inviteCodeChars[rand.nextInt(_inviteCodeChars.length)],
  ).join();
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

class GroupPoolRepository {
  final FirebaseFirestore _firestore;
  final String _uid;

  GroupPoolRepository({FirebaseFirestore? firestore, String? uid})
    : _firestore = firestore ?? FirebaseFirestore.instance,
      _uid = uid ?? FirebaseAuth.instance.currentUser!.uid;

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
      'entryMethod': 'manual',
      'createdAt': FieldValue.serverTimestamp(),
    });
    for (final entry in splitsByUid.entries) {
      final splitRef = _firestore.collection('expenseSplits').doc();
      batch.set(splitRef, {
        'expenseId': expenseRef.id,
        'groupId': groupId,
        'memberUid': entry.key,
        'amount': entry.value,
      });
    }
    await batch.commit();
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
