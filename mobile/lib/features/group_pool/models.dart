import 'package:cloud_firestore/cloud_firestore.dart';

enum SplitMethod { equal, custom, itemized }

SplitMethod _splitMethodFromString(String? value) {
  switch (value) {
    case 'custom':
      return SplitMethod.custom;
    case 'itemized':
      return SplitMethod.itemized;
    default:
      return SplitMethod.equal;
  }
}

String splitMethodToString(SplitMethod method) {
  switch (method) {
    case SplitMethod.equal:
      return 'equal';
    case SplitMethod.custom:
      return 'custom';
    case SplitMethod.itemized:
      return 'itemized';
  }
}

/// Mirrors the CP1 data dictionary's Group table. [memberUids] is
/// denormalized onto the group doc itself (alongside the normalized
/// `groupMembers` collection, which carries per-member display data) so
/// membership checks and "groups I'm in" queries don't need a join.
class GroupModel {
  final String id;
  final String name;
  final String ownerUid;
  final String inviteCode;
  final List<String> memberUids;
  final String currency;
  final DateTime createdAt;

  GroupModel({
    required this.id,
    required this.name,
    required this.ownerUid,
    required this.inviteCode,
    required this.memberUids,
    required this.currency,
    required this.createdAt,
  });

  factory GroupModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return GroupModel(
      id: doc.id,
      name: d['name'] as String? ?? '',
      ownerUid: d['ownerUid'] as String? ?? '',
      inviteCode: d['inviteCode'] as String? ?? '',
      memberUids: List<String>.from(d['memberUids'] as List? ?? const []),
      currency: d['currency'] as String? ?? 'MYR',
      createdAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}

/// Mirrors the CP1 data dictionary's GroupMember table.
class GroupMemberModel {
  final String id;
  final String groupId;
  final String uid;
  final String displayName;
  final String role;
  final DateTime joinedAt;
  final bool isPlaceholder;

  bool get isOwner => role == 'owner';

  GroupMemberModel({
    required this.id,
    required this.groupId,
    required this.uid,
    required this.displayName,
    required this.role,
    required this.joinedAt,
    required this.isPlaceholder,
  });

  String get initials {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) return '?';
    final parts = trimmed.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }

  factory GroupMemberModel.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return GroupMemberModel(
      id: doc.id,
      groupId: d['groupId'] as String? ?? '',
      uid: d['uid'] as String? ?? '',
      displayName: d['displayName'] as String? ?? 'Member',
      role: d['role'] as String? ?? 'member',
      joinedAt: (d['joinedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      isPlaceholder: d['isPlaceholder'] as bool? ?? false,
    );
  }
}

/// Mirrors the CP1 data dictionary's Expense table (Group Pool Agent).
class GroupExpenseModel {
  final String id;
  final String groupId;
  final String description;
  final double amount;
  final String currency;
  final String paidByUid;
  final SplitMethod splitMethod;
  final DateTime date;
  final String entryMethod;
  final DateTime createdAt;

  GroupExpenseModel({
    required this.id,
    required this.groupId,
    required this.description,
    required this.amount,
    required this.currency,
    required this.paidByUid,
    required this.splitMethod,
    required this.date,
    required this.entryMethod,
    required this.createdAt,
  });

  factory GroupExpenseModel.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data()!;
    return GroupExpenseModel(
      id: doc.id,
      groupId: d['groupId'] as String? ?? '',
      description: d['description'] as String? ?? '',
      amount: (d['amount'] as num?)?.toDouble() ?? 0,
      currency: d['currency'] as String? ?? 'MYR',
      paidByUid: d['paidByUid'] as String? ?? '',
      splitMethod: _splitMethodFromString(d['splitMethod'] as String?),
      date: (d['date'] as Timestamp?)?.toDate() ?? DateTime.now(),
      entryMethod: d['entryMethod'] as String? ?? 'manual',
      createdAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}

/// Mirrors the CP1 data dictionary's ExpenseSplit table — each member's
/// owed share of a single [GroupExpenseModel].
class ExpenseSplitModel {
  final String id;
  final String expenseId;
  final String groupId;
  final String memberUid;
  final double amount;

  ExpenseSplitModel({
    required this.id,
    required this.expenseId,
    required this.groupId,
    required this.memberUid,
    required this.amount,
  });

  factory ExpenseSplitModel.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data()!;
    return ExpenseSplitModel(
      id: doc.id,
      expenseId: d['expenseId'] as String? ?? '',
      groupId: d['groupId'] as String? ?? '',
      memberUid: d['memberUid'] as String? ?? '',
      amount: (d['amount'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// Mirrors the CP1 data dictionary's ExpenseItem table — a single receipt
/// line item assigned to one member, used only for an itemized-split
/// expense (FR-06j/k).
class GroupExpenseItemModel {
  final String id;
  final String expenseId;
  final String groupId;
  final String name;
  final double amount;
  final List<String> assignedToUids;

  GroupExpenseItemModel({
    required this.id,
    required this.expenseId,
    required this.groupId,
    required this.name,
    required this.amount,
    required this.assignedToUids,
  });

  factory GroupExpenseItemModel.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data()!;
    final legacyUid = d['assignedToUid'] as String?;
    return GroupExpenseItemModel(
      id: doc.id,
      expenseId: d['expenseId'] as String? ?? '',
      groupId: d['groupId'] as String? ?? '',
      name: d['name'] as String? ?? 'Item',
      amount: (d['amount'] as num?)?.toDouble() ?? 0,
      assignedToUids:
          (d['assignedToUids'] as List?)?.map((e) => e as String).toList() ??
          (legacyUid != null ? [legacyUid] : const []),
    );
  }
}

/// A recorded, already-paid transfer between two members (FR-06o). Only
/// paid transfers are persisted — the suggested-but-unpaid transfers shown
/// on the Settle Up screen are computed fresh each time, never stored.
class SettlementTransactionModel {
  final String id;
  final String groupId;
  final String fromUid;
  final String toUid;
  final double amount;
  final DateTime createdAt;

  SettlementTransactionModel({
    required this.id,
    required this.groupId,
    required this.fromUid,
    required this.toUid,
    required this.amount,
    required this.createdAt,
  });

  factory SettlementTransactionModel.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = doc.data()!;
    return SettlementTransactionModel(
      id: doc.id,
      groupId: d['groupId'] as String? ?? '',
      fromUid: d['fromUid'] as String? ?? '',
      toUid: d['toUid'] as String? ?? '',
      amount: (d['amount'] as num?)?.toDouble() ?? 0,
      createdAt: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
    );
  }
}
