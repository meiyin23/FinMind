import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/app_theme.dart';
import '../../core/avatar_colors.dart';
import '../../core/currency.dart';
import 'group_pool_repository.dart';
import 'models.dart';
import 'settlement.dart';
import 'settlement_pdf.dart';

/// Group Pool Agent — Settle Up (CP1 Fig 3.39 right panel). FR-06l-q.
class SettleUpScreen extends StatefulWidget {
  final GroupModel group;
  const SettleUpScreen({super.key, required this.group});

  @override
  State<SettleUpScreen> createState() => _SettleUpScreenState();
}

class _SettleUpScreenState extends State<SettleUpScreen> {
  final _repository = GroupPoolRepository();
  bool _isMarking = false;
  bool _isExporting = false;

  GroupMemberModel? _memberFor(List<GroupMemberModel> members, String uid) {
    for (final m in members) {
      if (m.uid == uid) return m;
    }
    return null;
  }

  Future<void> _markPaid(SettlementTransfer transfer) async {
    if (_isMarking) return;
    setState(() => _isMarking = true);
    try {
      await _repository.markSettlementPaid(
        groupId: widget.group.id,
        fromUid: transfer.fromUid,
        toUid: transfer.toUid,
        amount: transfer.amount,
      );
    } finally {
      if (mounted) setState(() => _isMarking = false);
    }
  }

  Future<void> _markAllPaid(List<SettlementTransfer> transfers) async {
    if (_isMarking || transfers.isEmpty) return;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Settle entire trip?'),
        content: Text(
          'This marks all ${transfers.length} transfer${transfers.length == 1 ? '' : 's'} '
          'below as paid.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Settle All'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isMarking = true);
    try {
      await _repository.markAllSettlementsPaid(
        groupId: widget.group.id,
        transfers: transfers,
      );
    } finally {
      if (mounted) setState(() => _isMarking = false);
    }
  }

  Future<void> _unsettle(SettlementTransactionModel settlement) async {
    if (_isMarking) return;
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Undo this settlement?'),
        content: const Text(
          'This transfer will move back to unpaid and count toward the '
          'balances again.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Undo'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isMarking = true);
    try {
      await _repository.unsettlePayment(settlement.id);
    } finally {
      if (mounted) setState(() => _isMarking = false);
    }
  }

  Future<void> _exportPdf(
    List<GroupMemberModel> members,
    List<SettlementTransfer> transfers,
    List<SettlementTransactionModel> paid,
    List<GroupExpenseModel> expenses,
    List<ExpenseSplitModel> splits,
  ) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final bytes = await buildSettlementPdf(
        group: widget.group,
        members: members,
        transfers: transfers,
        paid: paid,
        expenses: expenses,
        splits: splits,
      );
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'settle-up-${widget.group.name}.pdf',
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final symbol = currencySymbol(widget.group.currency);

    return Scaffold(
      appBar: AppBar(title: const Text('Settle Up')),
      body: SafeArea(
        child: StreamBuilder<List<GroupMemberModel>>(
          stream: _repository.groupMembers(widget.group.id),
          builder: (context, memberSnap) {
            final members = memberSnap.data ?? const <GroupMemberModel>[];
            return StreamBuilder<List<GroupExpenseModel>>(
              stream: _repository.groupExpenses(widget.group.id),
              builder: (context, expenseSnap) {
                return StreamBuilder<List<ExpenseSplitModel>>(
                  stream: _repository.groupExpenseSplits(widget.group.id),
                  builder: (context, splitSnap) {
                    return StreamBuilder<List<SettlementTransactionModel>>(
                      stream: _repository.settlementTransactions(
                        widget.group.id,
                      ),
                      builder: (context, settlementSnap) {
                        if (!expenseSnap.hasData ||
                            !splitSnap.hasData ||
                            !settlementSnap.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final netBalances = computeNetGroupBalances(
                          expenseSnap.data!,
                          splitSnap.data!,
                          settlementSnap.data!,
                        );
                        final transfers = computeMinimumTransfers(netBalances);
                        final paid = List<SettlementTransactionModel>.from(
                          settlementSnap.data!,
                        )..sort((a, b) => b.createdAt.compareTo(a.createdAt));

                        return ListView(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                          children: [
                            Text(
                              'Minimum transfers to clear every balance',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 16),
                            if (transfers.isEmpty)
                              Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.check_circle_rounded,
                                      color: AppTheme.accentOnSurface(scheme),
                                    ),
                                    const SizedBox(width: 10),
                                    const Text('Everyone is settled up!'),
                                  ],
                                ),
                              )
                            else
                              for (final transfer in transfers)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: _TransferTile(
                                    transfer: transfer,
                                    from: _memberFor(members, transfer.fromUid),
                                    to: _memberFor(members, transfer.toUid),
                                    symbol: symbol,
                                    scheme: scheme,
                                    isBusy: _isMarking,
                                    onMarkPaid: () => _markPaid(transfer),
                                  ),
                                ),
                            const SizedBox(height: 16),
                            if (transfers.isNotEmpty) ...[
                              FilledButton.icon(
                                onPressed: _isMarking
                                    ? null
                                    : () => _markAllPaid(transfers),
                                icon: const Icon(Icons.done_all_rounded),
                                label: const Text('Settle Entire Trip'),
                              ),
                              const SizedBox(height: 10),
                            ],
                            OutlinedButton.icon(
                              onPressed: _isExporting
                                  ? null
                                  : () => _exportPdf(
                                      members,
                                      transfers,
                                      paid,
                                      expenseSnap.data!,
                                      splitSnap.data!,
                                    ),
                              icon: _isExporting
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.picture_as_pdf_rounded),
                              label: const Text('Export PDF'),
                            ),
                            if (paid.isNotEmpty) ...[
                              const SizedBox(height: 28),
                              Text(
                                'SETTLED',
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 10),
                              for (final s in paid)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _PaidTile(
                                    settlement: s,
                                    from: _memberFor(members, s.fromUid),
                                    to: _memberFor(members, s.toUid),
                                    symbol: symbol,
                                    scheme: scheme,
                                    isBusy: _isMarking,
                                    onUnsettle: () => _unsettle(s),
                                  ),
                                ),
                            ],
                          ],
                        );
                      },
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _TransferTile extends StatelessWidget {
  final SettlementTransfer transfer;
  final GroupMemberModel? from;
  final GroupMemberModel? to;
  final String symbol;
  final ColorScheme scheme;
  final bool isBusy;
  final VoidCallback onMarkPaid;
  const _TransferTile({
    required this.transfer,
    required this.from,
    required this.to,
    required this.symbol,
    required this.scheme,
    required this.isBusy,
    required this.onMarkPaid,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          _MemberBadge(member: from, uid: transfer.fromUid),
          const SizedBox(width: 8),
          Icon(
            Icons.arrow_forward_rounded,
            size: 16,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          _MemberBadge(member: to, uid: transfer.toUid),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              '$symbol ${transfer.amount.toStringAsFixed(2)}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          OutlinedButton(
            onPressed: isBusy ? null : onMarkPaid,
            child: const Text('Mark Paid'),
          ),
        ],
      ),
    );
  }
}

class _PaidTile extends StatelessWidget {
  final SettlementTransactionModel settlement;
  final GroupMemberModel? from;
  final GroupMemberModel? to;
  final String symbol;
  final ColorScheme scheme;
  final bool isBusy;
  final VoidCallback onUnsettle;
  const _PaidTile({
    required this.settlement,
    required this.from,
    required this.to,
    required this.symbol,
    required this.scheme,
    required this.isBusy,
    required this.onUnsettle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Opacity(
            opacity: 0.6,
            child: Row(
              children: [
                _MemberBadge(member: from, uid: settlement.fromUid),
                const SizedBox(width: 8),
                Icon(
                  Icons.arrow_forward_rounded,
                  size: 14,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                _MemberBadge(member: to, uid: settlement.toUid),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Opacity(
              opacity: 0.6,
              child: Text(
                '$symbol ${settlement.amount.toStringAsFixed(2)}',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.lineThrough,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          Opacity(
            opacity: 0.6,
            child: Icon(
              Icons.check_circle_rounded,
              size: 18,
              color: AppTheme.accentOnSurface(scheme),
            ),
          ),
          const SizedBox(width: 4),
          Opacity(
            opacity: 0.6,
            child: Text(
              'Paid',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.accentOnSurface(scheme),
              ),
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            onPressed: isBusy ? null : onUnsettle,
            icon: Icon(
              Icons.undo_rounded,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
            tooltip: 'Undo',
          ),
        ],
      ),
    );
  }
}

class _MemberBadge extends StatelessWidget {
  final GroupMemberModel? member;
  final String uid;
  const _MemberBadge({required this.member, required this.uid});

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: 13,
      backgroundColor: avatarColorFor(uid),
      child: Text(
        member?.initials ?? '?',
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
