import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/avatar_colors.dart';
import '../../core/currency.dart';
import 'add_group_expense_screen.dart';
import 'expense_detail_screen.dart';
import 'group_pool_repository.dart';
import 'group_settings_screen.dart';
import 'models.dart';
import 'settle_up_screen.dart';

/// Group Pool Agent — Group detail: Expenses/Members tabs (CP1 Fig 3.39).
class GroupDetailScreen extends StatefulWidget {
  final GroupModel group;
  const GroupDetailScreen({super.key, required this.group});

  @override
  State<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends State<GroupDetailScreen>
    with SingleTickerProviderStateMixin {
  final _repository = GroupPoolRepository();
  late final _tabController = TabController(length: 2, vsync: this);

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.group.name),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => SettleUpScreen(group: widget.group),
              ),
            ),
            child: const Text('Settle Up'),
          ),
          IconButton(
            tooltip: 'Group Settings',
            icon: const Icon(Icons.settings_rounded),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => GroupSettingsScreen(
                  group: widget.group,
                  isOwner: widget.group.ownerUid == uid,
                ),
              ),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Expenses'),
            Tab(text: 'Members'),
          ],
        ),
      ),
      body: SafeArea(
        child: TabBarView(
          controller: _tabController,
          children: [
            _ExpensesTab(
              group: widget.group,
              repository: _repository,
              scheme: scheme,
            ),
            _MembersTab(
              group: widget.group,
              repository: _repository,
              currentUid: uid,
              scheme: scheme,
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpensesTab extends StatelessWidget {
  final GroupModel group;
  final GroupPoolRepository repository;
  final ColorScheme scheme;
  const _ExpensesTab({
    required this.group,
    required this.repository,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<GroupMemberModel>>(
      stream: repository.groupMembers(group.id),
      builder: (context, memberSnap) {
        final members = memberSnap.data ?? const <GroupMemberModel>[];
        final nameByUid = {for (final m in members) m.uid: m.displayName};

        return Column(
          children: [
            Expanded(
              child: StreamBuilder<List<GroupExpenseModel>>(
                stream: repository.groupExpenses(group.id),
                builder: (context, snapshot) {
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final expenses = snapshot.data!;
                  if (expenses.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Text(
                          'No expenses yet. Tap "Add Expense" to log the first one.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    itemCount: expenses.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final expense = expenses[index];
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ExpenseDetailScreen(
                              group: group,
                              expense: expense,
                              members: members,
                            ),
                          ),
                        ),
                        child: _ExpenseTile(
                          expense: expense,
                          paidByName: nameByUid[expense.paidByUid] ?? 'Someone',
                          scheme: scheme,
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: FilledButton.icon(
                onPressed: members.isEmpty
                    ? null
                    : () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AddGroupExpenseScreen(
                            group: group,
                            members: members,
                          ),
                        ),
                      ),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add Expense'),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ExpenseTile extends StatelessWidget {
  final GroupExpenseModel expense;
  final String paidByName;
  final ColorScheme scheme;
  const _ExpenseTile({
    required this.expense,
    required this.paidByName,
    required this.scheme,
  });

  String get _splitLabel {
    switch (expense.splitMethod) {
      case SplitMethod.equal:
        return 'Equal split';
      case SplitMethod.custom:
        return 'Custom split';
      case SplitMethod.itemized:
        return 'Itemized split';
    }
  }

  @override
  Widget build(BuildContext context) {
    final symbol = currencySymbol(expense.currency);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expense.description,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  'Paid by $paidByName · $_splitLabel',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Text(
            '$symbol ${expense.amount.toStringAsFixed(2)}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _MembersTab extends StatelessWidget {
  final GroupModel group;
  final GroupPoolRepository repository;
  final String currentUid;
  final ColorScheme scheme;
  const _MembersTab({
    required this.group,
    required this.repository,
    required this.currentUid,
    required this.scheme,
  });

  bool get _iAmOwner => group.ownerUid == currentUid;

  Future<void> _copyInviteCode(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: group.inviteCode));
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Invite code copied.')));
    }
  }

  Future<void> _shareInviteLink(BuildContext context) async {
    final link = 'finmind://join?code=${group.inviteCode}';
    final box = context.findRenderObject() as RenderBox?;
    await Share.share(
      'Join my FinMind group "${group.name}"! Tap this link to join: $link\n\n'
      'Or enter code ${group.inviteCode} manually in the app.',
      subject: 'Join ${group.name} on FinMind',
      sharePositionOrigin: box != null
          ? box.localToGlobal(Offset.zero) & box.size
          : null,
    );
  }

  Future<void> _addPlaceholderMember(BuildContext context) async {
    final controller = TextEditingController();
    final name = await showCupertinoDialog<String>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Add member'),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: CupertinoTextField(
            controller: controller,
            autofocus: true,
            placeholder: 'Name, e.g. Alex (no account)',
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      await repository.addPlaceholderMember(
        groupId: group.id,
        displayName: name,
      );
    }
  }

  Future<void> _confirmRemove(
    BuildContext context,
    GroupMemberModel member,
  ) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Remove member?'),
        content: Text('${member.displayName} will lose access to this group.'),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await repository.removeMember(
        groupId: group.id,
        memberDocId: member.id,
        memberUid: member.uid,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      children: [
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _copyInviteCode(context),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Invite code',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        group.inviteCode,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 16,
                          letterSpacing: 2,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.copy_rounded,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                IconButton(
                  tooltip: 'Share invite link',
                  onPressed: () => _shareInviteLink(context),
                  icon: Icon(
                    Icons.ios_share_rounded,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_iAmOwner) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => _addPlaceholderMember(context),
            icon: const Icon(Icons.person_add_rounded, size: 18),
            label: const Text('Add member'),
          ),
        ],
        const SizedBox(height: 16),
        StreamBuilder<List<GroupMemberModel>>(
          stream: repository.groupMembers(group.id),
          builder: (context, snapshot) {
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final members = snapshot.data!;
            return Column(
              children: [
                for (final member in members)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: avatarColorFor(member.uid),
                            child: Text(
                              member.initials,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              member.displayName,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (member.isPlaceholder)
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: Text(
                                'No account',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          if (member.isOwner)
                            Text(
                              'Owner',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.onSurfaceVariant,
                              ),
                            )
                          else if (_iAmOwner)
                            IconButton(
                              onPressed: () => _confirmRemove(context, member),
                              icon: Icon(
                                Icons.person_remove_rounded,
                                size: 20,
                                color: scheme.error,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
