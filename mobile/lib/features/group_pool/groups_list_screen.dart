import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../core/avatar_colors.dart';
import '../../core/currency.dart';
import '../../core/dialogs.dart';
import '../../core/semantic_colors.dart';
import '../subscription/paywall_launcher.dart';
import '../subscription/subscription_constants.dart';
import '../subscription/subscription_repository.dart';
import '../subscription/subscription_status.dart';
import 'group_detail_screen.dart';
import 'group_pool_repository.dart';
import 'models.dart';

/// Group Pool Agent — Groups list (CP1 Fig 3.38).
class GroupsListScreen extends StatefulWidget {
  const GroupsListScreen({super.key});

  @override
  State<GroupsListScreen> createState() => _GroupsListScreenState();
}

class _GroupsListScreenState extends State<GroupsListScreen> {
  final _repository = GroupPoolRepository();
  final _subscriptionRepository = SubscriptionRepository();

  // Cached purely so the "create group" sheet can tell instantly whether the
  // free-tier cap is already reached, without waiting on a Cloud Run round
  // trip just to be told no. Both streams are already backed by local
  // Firestore snapshots, so this adds no extra latency. The backend's own
  // check in /groups/create remains the real enforcement.
  List<GroupModel> _groups = const [];
  bool _groupPoolActive = false;
  StreamSubscription<List<GroupModel>>? _groupsSub;
  StreamSubscription<SubscriptionStatus>? _statusSub;

  @override
  void initState() {
    super.initState();
    _groupsSub = _repository.myGroups().listen(
      (groups) => setState(() => _groups = groups),
    );
    _statusSub = _subscriptionRepository.watchStatus().listen(
      (status) => setState(() => _groupPoolActive = status.groupPoolActive),
    );
  }

  @override
  void dispose() {
    _groupsSub?.cancel();
    _statusSub?.cancel();
    super.dispose();
  }

  Future<void> _openCreateJoinSheet() async {
    final scheme = Theme.of(context).colorScheme;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final ownedCount = _groups.where((g) => g.ownerUid == uid).length;
    final atFreeLimit = !_groupPoolActive && ownedCount >= freeGroupLimit;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
          ),
          child: SafeArea(
            child: _CreateJoinGroupSheet(
              repository: _repository,
              scheme: scheme,
              atFreeLimit: atFreeLimit,
              onError: (message) => showMessageDialog(
                context,
                title: 'Could not join',
                message: message,
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Padding(
          padding: const EdgeInsets.only(left: 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Groups'),
              Text(
                'Group Pool Agent',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.accentOnSurface(scheme),
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            onPressed: _openCreateJoinSheet,
            icon: Icon(
              Icons.add_circle_rounded,
              color: AppTheme.accentOnSurface(scheme),
              size: 28,
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: StreamBuilder<List<GroupModel>>(
          stream: _repository.myGroups(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    'Could not load groups: ${snapshot.error}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.error),
                  ),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final groups = snapshot.data!;
            if (groups.isEmpty) {
              return _EmptyGroups(
                scheme: scheme,
                onCreate: _openCreateJoinSheet,
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              itemCount: groups.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final group = groups[index];
                return _GroupCard(
                  group: group,
                  currentUid: uid,
                  repository: _repository,
                  scheme: scheme,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => GroupDetailScreen(group: group),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _EmptyGroups extends StatelessWidget {
  final ColorScheme scheme;
  final VoidCallback onCreate;
  const _EmptyGroups({required this.scheme, required this.onCreate});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.groups_rounded,
              size: 40,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              "You're not in any groups yet.",
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onCreate,
              child: const Text('Create or Join a Group'),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupCard extends StatelessWidget {
  final GroupModel group;
  final String currentUid;
  final GroupPoolRepository repository;
  final ColorScheme scheme;
  final VoidCallback onTap;
  const _GroupCard({
    required this.group,
    required this.currentUid,
    required this.repository,
    required this.scheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final symbol = currencySymbol(group.currency);

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    group.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ),
                StreamBuilder<List<GroupMemberModel>>(
                  stream: repository.groupMembers(group.id),
                  builder: (context, snap) {
                    final count = snap.data?.length ?? group.memberUids.length;
                    return Text(
                      '$count member${count == 1 ? '' : 's'}',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
            StreamBuilder<List<GroupMemberModel>>(
              stream: repository.groupMembers(group.id),
              builder: (context, memberSnap) {
                final members = memberSnap.data ?? const <GroupMemberModel>[];
                return StreamBuilder<List<GroupExpenseModel>>(
                  stream: repository.groupExpenses(group.id),
                  builder: (context, expenseSnap) {
                    return StreamBuilder<List<ExpenseSplitModel>>(
                      stream: repository.groupExpenseSplits(group.id),
                      builder: (context, splitSnap) {
                        return StreamBuilder<List<SettlementTransactionModel>>(
                          stream: repository.settlementTransactions(group.id),
                          builder: (context, settlementSnap) {
                            final balances = computeNetGroupBalances(
                              expenseSnap.data ?? const [],
                              splitSnap.data ?? const [],
                              settlementSnap.data ?? const [],
                            );
                            final myBalance = balances[currentUid] ?? 0;
                            return Row(
                              children: [
                                Expanded(
                                  child: _MemberAvatars(
                                    members: members,
                                    scheme: scheme,
                                  ),
                                ),
                                _BalanceLabel(
                                  balance: myBalance,
                                  symbol: symbol,
                                  scheme: scheme,
                                ),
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
          ],
        ),
      ),
    );
  }
}

class _MemberAvatars extends StatelessWidget {
  final List<GroupMemberModel> members;
  final ColorScheme scheme;
  const _MemberAvatars({required this.members, required this.scheme});

  @override
  Widget build(BuildContext context) {
    const maxShown = 3;
    final shown = members.take(maxShown).toList();
    final overflow = members.length - shown.length;
    return SizedBox(
      height: 28,
      child: Stack(
        children: [
          for (final (i, member) in shown.indexed)
            Positioned(
              left: i * 20.0,
              child: _InitialsCircle(
                initials: member.initials,
                color: avatarColorFor(member.uid),
              ),
            ),
          if (overflow > 0)
            Positioned(
              left: shown.length * 20.0,
              child: _InitialsCircle(
                initials: '+$overflow',
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _InitialsCircle extends StatelessWidget {
  final String initials;
  final Color color;
  const _InitialsCircle({required this.initials, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFF1A1F1C), width: 2),
      ),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _BalanceLabel extends StatelessWidget {
  final double balance;
  final String symbol;
  final ColorScheme scheme;
  const _BalanceLabel({
    required this.balance,
    required this.symbol,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    if (balance.abs() < 0.01) {
      return Text(
        'Settled up',
        style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
      );
    }
    final owed = balance > 0;
    return Text(
      owed
          ? "You're owed $symbol ${balance.abs().toStringAsFixed(2)}"
          : 'You owe $symbol ${balance.abs().toStringAsFixed(2)}',
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: owed ? incomeColor : expenseColor,
      ),
    );
  }
}

class _CreateJoinGroupSheet extends StatefulWidget {
  final GroupPoolRepository repository;
  final ColorScheme scheme;
  final bool atFreeLimit;
  final ValueChanged<String> onError;
  const _CreateJoinGroupSheet({
    required this.repository,
    required this.scheme,
    required this.atFreeLimit,
    required this.onError,
  });

  @override
  State<_CreateJoinGroupSheet> createState() => _CreateJoinGroupSheetState();
}

class _CreateJoinGroupSheetState extends State<_CreateJoinGroupSheet> {
  final _nameController = TextEditingController();
  final _codeController = TextEditingController();
  bool _isCreating = false;
  bool _isJoining = false;

  @override
  void dispose() {
    _nameController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _isCreating) return;
    const limitMessage =
        'The free plan is limited to $freeGroupLimit groups. Delete one, or upgrade to the Group Pool plan for unlimited groups.';
    if (widget.atFreeLimit) {
      // Already known locally (owned-group count + subscription status, both
      // cached from Firestore snapshots) — show the paywall instantly instead
      // of waiting on a Cloud Run round trip just to be told no.
      await showLimitReachedDialog(
        context,
        trigger: PaywallTrigger.groupLimit,
        message: limitMessage,
      );
      return;
    }
    setState(() => _isCreating = true);
    try {
      await widget.repository.createGroup(name);
      if (mounted) Navigator.pop(context);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.statusCode == 402) {
        await showLimitReachedDialog(
          context,
          trigger: PaywallTrigger.groupLimit,
          message: e.detail ?? limitMessage,
        );
        return;
      }
      widget.onError(e.detail ?? 'Could not create group.');
    } catch (e) {
      if (mounted) widget.onError('Could not create group. Please try again.');
    } finally {
      if (mounted) setState(() => _isCreating = false);
    }
  }

  Future<void> _join() async {
    if (_isJoining) return;
    setState(() => _isJoining = true);
    try {
      final error = await widget.repository.joinGroupByCode(
        _codeController.text,
      );
      if (!mounted) return;
      if (error != null) {
        widget.onError(error);
      } else {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) widget.onError('Could not join: $e');
    } finally {
      if (mounted) setState(() => _isJoining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = widget.scheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'New Group',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _nameController,
            decoration: const InputDecoration(
              labelText: 'Group name',
              hintText: 'e.g. Penang Trip',
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _isCreating ? null : _create,
            child: _isCreating
                ? SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: scheme.onPrimary,
                    ),
                  )
                : const Text('Create & Get Invite Code'),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: Divider(color: scheme.outlineVariant)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  'or',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
              Expanded(child: Divider(color: scheme.outlineVariant)),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  controller: _codeController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Enter invite code',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(72, 48),
                  ),
                  onPressed: _isJoining ? null : _join,
                  child: _isJoining
                      ? SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: scheme.onPrimary,
                          ),
                        )
                      : const Text('Join'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
