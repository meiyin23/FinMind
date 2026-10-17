import 'dart:math';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../core/currency.dart';
import '../auth/auth_repository.dart';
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
  final _scrollController = ScrollController();
  final List<_ChatMessage> _messages = [];
  bool _isLoading = false;
  String _currencyCode = 'MYR';

  late final String _firstName;

  @override
  void initState() {
    super.initState();
    final user = FirebaseAuth.instance.currentUser;
    _firstName = user?.displayName?.trim().split(' ').first ?? 'there';
    AuthRepository().homeCurrencyStream().first.then((code) {
      if (mounted) setState(() => _currencyCode = code);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  static const _maxHistoryTurns = 4;

  /// Recent turns of this chat session (FR-05g) — kept only in memory for
  /// as long as this screen is open, never persisted, and capped so a long
  /// session doesn't keep growing the request sent on every new question.
  List<Map<String, String>> _recentHistory() {
    final turns = _messages
        .where((m) => !m.isError)
        .map((m) => {'role': m.isUser ? 'user' : 'assistant', 'content': m.text})
        .toList();
    final maxMessages = _maxHistoryTurns * 2;
    if (turns.length <= maxMessages) return turns;
    return turns.sublist(turns.length - maxMessages);
  }

  Future<void> _send([String? text]) async {
    final question = (text ?? _controller.text).trim();
    if (question.isEmpty || _isLoading) return;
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
            result: result.intent == 'advice' ? null : result,
          ),
        );
      });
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
            text: 'Something went wrong: $e',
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
    final symbol = currencySymbol(_currencyCode);
    final greeting = _ChatMessage(
      isUser: false,
      text:
          'Hi $_firstName! Ask me things like "Can I afford AirPods for '
          '$symbol 599 this month?" and I\'ll check the impact on your '
          'budget before you spend.',
    );

    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Ask FinMind'),
            Text(
              'Spending Forecast Agent',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: scheme.primary,
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            _DisclaimerBanner(scheme: scheme),
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                itemCount: 1 + _messages.length + (_isLoading ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return _MessageBubble(message: greeting, scheme: scheme);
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
              enabled: !_isLoading,
              currencyCode: _currencyCode,
              onSend: () => _send(),
              scheme: scheme,
            ),
          ],
        ),
      ),
    );
  }
}

class _DisclaimerBanner extends StatelessWidget {
  final ColorScheme scheme;
  const _DisclaimerBanner({required this.scheme});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: scheme.surfaceContainerHighest,
      child: Row(
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'AI-generated estimates for informational purposes only — not financial advice.',
              style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
            ),
          ),
        ],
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
        return (scheme.primary, 'Safe');
      case RiskLevel.caution:
        return (const Color(0xFFE0A25C), 'Caution');
      case RiskLevel.overBudget:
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
  final bool enabled;
  final String currencyCode;
  final VoidCallback onSend;
  final ColorScheme scheme;
  const _InputBar({
    required this.controller,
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
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              enabled: enabled,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              decoration: InputDecoration(
                hintText: 'Can I afford $symbol 599?',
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
    );
  }
}
