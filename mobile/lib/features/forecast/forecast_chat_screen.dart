import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/app_theme.dart';
import '../../core/currency.dart';
import '../../core/semantic_colors.dart';
import '../../core/tap_scale.dart';
import '../subscription/paywall_launcher.dart';
import '../subscription/subscription_constants.dart';
import '../subscription/subscription_repository.dart';
import '../subscription/usage_indicator.dart';
import 'forecast_repository.dart';

class _ChatMessage {
  final bool isUser;
  final String text;
  final ForecastResult? result;
  final bool isError;
  _ChatMessage({
    required this.isUser,
    required this.text,
    this.result,
    this.isError = false,
  });
}

/// Spending Forecast Agent chat screen (FR-05a-d, CP1 Fig 3.37).
class ForecastChatScreen extends StatefulWidget {
  const ForecastChatScreen({super.key});

  @override
  State<ForecastChatScreen> createState() => _ForecastChatScreenState();
}

class _ForecastChatScreenState extends State<ForecastChatScreen> {
  final _repository = ForecastRepository();
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  final _scrollController = ScrollController();
  final List<_ChatMessage> _messages = [];
  bool _isLoading = false;
  static const _currencyCode = 'MYR';

  late final String _firstName;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    _firstName = user?.displayName?.trim().split(' ').first ?? 'there';
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _prefill(String text) {
    _controller.text = text;
    _controller.selection = TextSelection.collapsed(offset: text.length);
    _focusNode.requestFocus();
  }

  static const _maxHistoryTurns = 4;

  /// Recent turns of this chat session (FR-05g) — kept only in memory for
  /// as long as this screen is open, never persisted, and capped so a long
  /// session doesn't keep growing the request sent on every new question.
  List<Map<String, String>> _recentHistory() {
    final turns = _messages
        .where((m) => !m.isError)
        .map(
          (m) => {'role': m.isUser ? 'user' : 'assistant', 'content': m.text},
        )
        .toList();
    final maxMessages = _maxHistoryTurns * 2;
    if (turns.length <= maxMessages) return turns;
    return turns.sublist(turns.length - maxMessages);
  }

  Future<void> _send([String? text]) async {
    final question = (text ?? _controller.text).trim();
    if (question.isEmpty || _isLoading) return;
    if (!await SubscriptionRepository().canForecast()) {
      if (!mounted) return;
      await showLimitReachedDialog(
        context,
        trigger: PaywallTrigger.forecastLimit,
        message:
            'You\'ve used all $freeForecastLimit free Forecast Agent '
            'questions for this month. Upgrade for unlimited budget insights.',
      );
      return;
    }
    final history = _recentHistory();
    setState(() {
      _messages.add(_ChatMessage(isUser: true, text: question));
      _isLoading = true;
      _controller.clear();
    });
    _scrollToEnd();
    try {
      final result = await _repository.query(question, history: history);
      setState(() {
        _messages.add(
          _ChatMessage(
            isUser: false,
            text: result.explanation,
            result: (result.intent == 'advice' || result.intent == 'off_topic')
                ? null
                : result,
          ),
        );
      });
    } on SubscriptionRequiredException {
      setState(() => _messages.removeLast());
      if (!mounted) return;
      await showLimitReachedDialog(
        context,
        trigger: PaywallTrigger.forecastLimit,
        message:
            'You\'ve used all $freeForecastLimit free Forecast Agent '
            'questions for this month. Upgrade for unlimited budget insights.',
      );
    } on ForecastUnavailableException catch (e) {
      setState(
        () => _messages.add(
          _ChatMessage(isUser: false, text: e.message, isError: true),
        ),
      );
    } on ForecastQueryException catch (e) {
      setState(
        () => _messages.add(
          _ChatMessage(isUser: false, text: e.message, isError: true),
        ),
      );
    } catch (e) {
      setState(
        () => _messages.add(
          _ChatMessage(
            isUser: false,
            text: e is NetworkException
                ? e.message
                : 'Something went wrong. Please try again.',
            isError: true,
          ),
        ),
      );
    } finally {
      setState(() => _isLoading = false);
      _scrollToEnd();
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topCenter,
            radius: 1.3,
            colors: [scheme.primary.withValues(alpha: 0.14), scheme.surface],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Ask FinMind',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      'Spending Forecast Agent',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.accentOnSurface(scheme),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const UsageIndicator(kind: UsageIndicatorKind.forecast),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                  itemCount: 1 + _messages.length + (_isLoading ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return _HeroSection(
                        firstName: _firstName,
                        scheme: scheme,
                        focusNode: _focusNode,
                        onQuickSend: (text) => _send(text),
                        onPrefill: _prefill,
                      );
                    }
                    final messageIndex = index - 1;
                    if (messageIndex < _messages.length) {
                      return _MessageBubble(
                        message: _messages[messageIndex],
                        scheme: scheme,
                      );
                    }
                    return const _TypingBubble();
                  },
                ),
              ),
              _InputBar(
                controller: _controller,
                focusNode: _focusNode,
                enabled: !_isLoading,
                currencyCode: _currencyCode,
                onSend: () => _send(),
                scheme: scheme,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(16),
        ),
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final _ChatMessage message;
  final ColorScheme scheme;
  const _MessageBubble({required this.message, required this.scheme});

  @override
  Widget build(BuildContext context) {
    if (message.result != null) {
      final result = message.result!;
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.86,
          ),
          margin: const EdgeInsets.only(bottom: 12),
          child: result.intent == 'stats'
              ? _StatsResultCard(
                  result: result,
                  explanation: message.text,
                  scheme: scheme,
                )
              : _ForecastResultCard(
                  result: result,
                  explanation: message.text,
                  scheme: scheme,
                ),
        ),
      );
    }

    final isUser = message.isUser;
    final bubbleColor = isUser
        ? scheme.primary
        : message.isError
        ? scheme.errorContainer
        : scheme.surfaceContainerHighest;
    final textColor = isUser
        ? scheme.onPrimary
        : message.isError
        ? scheme.onErrorContainer
        : scheme.onSurface;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(message.text, style: TextStyle(color: textColor)),
      ),
    );
  }
}

class _ForecastResultCard extends StatelessWidget {
  final ForecastResult result;
  final String explanation;
  final ColorScheme scheme;
  const _ForecastResultCard({
    required this.result,
    required this.explanation,
    required this.scheme,
  });

  (Color, String) _riskStyle() {
    switch (result.riskLevel) {
      case RiskLevel.safe:
        return (incomeColor, 'Safe');
      case RiskLevel.caution:
        return (const Color(0xFFE0A25C), 'Caution');
      case RiskLevel.overBudget:
        if (result.purchaseIsDecidingFactor == false) {
          return (const Color(0xFFE0A25C), 'Pace: Over Budget');
        }
        return (scheme.error, 'Over Budget');
      case null:
        return (scheme.onSurfaceVariant, '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final (color, label) = _riskStyle();
    final symbol = currencySymbol(result.currency);
    final budgetLimit = result.budgetLimit!;
    final isHeadroom =
        result.purchaseAmount == null && result.estimatedPriceHigh == null;
    final referenceRemaining = isHeadroom
        ? result.safeToSpend!
        : result.projectedRemainingAtMonthEnd!;
    final fraction = budgetLimit <= 0
        ? 1.0
        : ((budgetLimit - referenceRemaining) / budgetLimit).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Here's what I found:",
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          Center(
            child: SizedBox(
              width: 170,
              height: 95,
              child: CustomPaint(
                painter: _GaugePainter(
                  fraction: fraction,
                  color: color,
                  trackColor: scheme.outline.withValues(alpha: 0.3),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (result.purchaseAmount != null)
            _StatRow(
              label: 'Balance after purchase',
              value:
                  '$symbol ${result.remainingAfterPurchase!.toStringAsFixed(2)}',
              scheme: scheme,
            )
          else if (result.estimatedPriceHigh != null) ...[
            _StatRow(
              label: 'Estimated price',
              value:
                  '$symbol ${result.estimatedPriceLow!.toStringAsFixed(2)} – '
                  '$symbol ${result.estimatedPriceHigh!.toStringAsFixed(2)}',
              scheme: scheme,
            ),
            _StatRow(
              label: 'Balance after purchase',
              value:
                  '$symbol ${result.remainingAfterPurchase!.toStringAsFixed(2)}',
              scheme: scheme,
            ),
          ] else ...[
            _StatRow(
              label: 'Remaining this month',
              value: '$symbol ${result.safeToSpend!.toStringAsFixed(2)}',
              scheme: scheme,
            ),
            _StatRow(
              label: 'Daily allowance',
              value: '$symbol ${result.dailyAllowance!.toStringAsFixed(2)}/day',
              scheme: scheme,
            ),
          ],
          if (!isHeadroom)
            _StatRow(
              label: 'Left by month end',
              value:
                  '$symbol ${result.projectedRemainingAtMonthEnd!.toStringAsFixed(2)}',
              scheme: scheme,
            ),
          const SizedBox(height: 8),
          Text(
            explanation,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (result.insufficientHistory == true) ...[
            const SizedBox(height: 8),
            Text(
              'Based on only ${result.daysOfHistoryAvailable} day(s) of transaction '
              'history — treat as a rough estimate.',
              style: TextStyle(
                fontSize: 11,
                fontStyle: FontStyle.italic,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StatsResultCard extends StatelessWidget {
  final ForecastResult result;
  final String explanation;
  final ColorScheme scheme;
  const _StatsResultCard({
    required this.result,
    required this.explanation,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    final symbol = currencySymbol(result.currency);
    final categoryLabel = result.categoryLabel ?? 'overall';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Here's what I found:",
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          _StatRow(
            label: 'Average ($categoryLabel)',
            value: '$symbol ${(result.averageAmount ?? 0).toStringAsFixed(2)}',
            scheme: scheme,
          ),
          _StatRow(
            label: 'Based on',
            value:
                '${result.transactionCount ?? 0} transaction(s) / '
                '${result.windowDays ?? 0} days',
            scheme: scheme,
          ),
          const SizedBox(height: 8),
          Text(
            explanation,
            style: TextStyle(
              color: scheme.onSurface,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  final String label;
  final String value;
  final ColorScheme scheme;
  const _StatRow({
    required this.label,
    required this.value,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 142,
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Paints a semicircular gauge arc, matching CP1 Fig 3.37's budget-impact
/// visual — a track arc plus a colored fill arc proportional to [fraction].
class _GaugePainter extends CustomPainter {
  final double fraction;
  final Color color;
  final Color trackColor;
  _GaugePainter({
    required this.fraction,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = size.height * 0.26;
    final radius = (size.width - strokeWidth) / 2;
    final center = Offset(size.width / 2, size.height - strokeWidth / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    final fillPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, pi, pi, false, trackPaint);
    if (fraction > 0) {
      canvas.drawArc(rect, pi, pi * fraction.clamp(0.0, 1.0), false, fillPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _GaugePainter oldDelegate) =>
      oldDelegate.fraction != fraction || oldDelegate.color != color;
}

class _InputBar extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool enabled;
  final String currencyCode;
  final VoidCallback onSend;
  final ColorScheme scheme;
  const _InputBar({
    required this.controller,
    this.focusNode,
    required this.enabled,
    required this.currencyCode,
    required this.onSend,
    required this.scheme,
  });

  @override
  Widget build(BuildContext context) {
    final symbol = currencySymbol(currencyCode);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'AI-generated estimates — not financial advice.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: controller,
                  focusNode: focusNode,
                  enabled: enabled,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => onSend(),
                  decoration: InputDecoration(
                    hintText: 'Can I afford $symbol 599?',
                    filled: true,
                    fillColor: scheme.surfaceContainerHighest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide(
                        color: AppTheme.accentOnSurface(scheme),
                        width: 1.5,
                      ),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filled(
                onPressed: enabled ? onSend : null,
                icon: const Icon(Icons.arrow_forward_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroSection extends StatelessWidget {
  final String firstName;
  final ColorScheme scheme;
  final FocusNode focusNode;
  final ValueChanged<String> onQuickSend;
  final ValueChanged<String> onPrefill;
  const _HeroSection({
    required this.firstName,
    required this.scheme,
    required this.focusNode,
    required this.onQuickSend,
    required this.onPrefill,
  });

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 24, 8, 24),
      child: Column(
        children: [
          const _HeroOrb(),
          const SizedBox(height: 28),
          Text(
            'Hi $firstName\nHow Can I Help You?',
            textAlign: TextAlign.center,
            style: textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Your smart budget assistant',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 14),
          ),
          const SizedBox(height: 32),
          Row(
            children: [
              Expanded(
                child: _SuggestionChip(
                  icon: Icons.shopping_bag_outlined,
                  label: 'Can I Afford This?',
                  scheme: scheme,
                  onTap: () => onPrefill('Can I afford '),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SuggestionChip(
                  icon: Icons.account_balance_wallet_outlined,
                  label: 'Safe To Spend',
                  scheme: scheme,
                  onTap: () => onQuickSend(
                    'How much can I safely spend for the rest of '
                    'this month?',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _SuggestionChip(
                  icon: Icons.bar_chart_rounded,
                  label: 'Spending Average',
                  scheme: scheme,
                  onTap: () =>
                      onQuickSend("What's my average spending this month?"),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SuggestionChip(
                  icon: Icons.chat_bubble_outline_rounded,
                  label: 'Chat Freely',
                  scheme: scheme,
                  onTap: () => focusNode.requestFocus(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: _SuggestionChip(
              icon: Icons.trending_up_rounded,
              label: 'Review My Budget Pace',
              scheme: scheme,
              onTap: () =>
                  onQuickSend('Am I on track with my budget this month?'),
            ),
          ),
        ],
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final ColorScheme scheme;
  final VoidCallback onTap;
  const _SuggestionChip({
    required this.icon,
    required this.label,
    required this.scheme,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return TapScale(
      child: Material(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: AppTheme.accentOnSurface(scheme)),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeroOrb extends StatefulWidget {
  const _HeroOrb();

  @override
  State<_HeroOrb> createState() => _HeroOrbState();
}

class _HeroOrbState extends State<_HeroOrb>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 4),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_controller.value);
        return SizedBox(
          width: 190,
          height: 190,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 150 + t * 24,
                height: 150 + t * 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      scheme.primary.withValues(alpha: 0.30 + t * 0.10),
                      scheme.primary.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
              Container(
                width: 108,
                height: 108,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    center: const Alignment(-0.35, -0.35),
                    colors: [
                      Color.lerp(scheme.primary, Colors.white, 0.55)!,
                      scheme.primary,
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: scheme.primary.withValues(alpha: 0.45),
                      blurRadius: 28,
                      spreadRadius: 1,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
